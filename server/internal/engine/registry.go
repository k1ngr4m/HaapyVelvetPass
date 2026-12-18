package engine

import (
	"fmt"
	"sync"

	"velvetpass/server/internal/protocol"
)

// Registry holds all registered tabletop game engines.
type Registry struct {
	mu      sync.RWMutex
	order   []string
	engines map[string]GameEngine
}

func NewRegistry() *Registry {
	return &Registry{
		engines: make(map[string]GameEngine),
	}
}

func (r *Registry) Register(e GameEngine) {
	r.mu.Lock()
	defer r.mu.Unlock()
	id := e.ID()
	if _, exists := r.engines[id]; !exists {
		r.order = append(r.order, id)
	}
	r.engines[id] = e
}

func (r *Registry) Get(id string) (GameEngine, bool) {
	r.mu.RLock()
	defer r.mu.RUnlock()
	e, ok := r.engines[id]
	return e, ok
}

func (r *Registry) Default() (GameEngine, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()
	if len(r.order) == 0 {
		return nil, fmt.Errorf("no game engines registered")
	}
	return r.engines[r.order[0]], nil
}

func (r *Registry) ListMeta() []protocol.GameMeta {
	r.mu.RLock()
	defer r.mu.RUnlock()
	list := make([]protocol.GameMeta, 0, len(r.order))
	for _, id := range r.order {
		list = append(list, r.engines[id].Meta())
	}
	return list
}
